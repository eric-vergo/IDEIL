/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.Term.Input
import Ideil.Lang.AbbrevTable

/-!
# Unicode abbreviations: lookup and the pure input state machine

`docs/plan2/editor.md` section 2. Typing `\` starts a *pending* abbreviation; the keys typed after
it are fed to `step`, which says what to do with the buffer. Nothing here touches `State`: the
editor calls `step` at the top of its normal-key handler while `doc.abbrev? = some p` and applies
the outcome.

How the caller interprets an `Outcome` (the key `k` passed to `step` has *not* been applied yet;
the buffer holds `\` followed by `text`, ending at the cursor):

* `keep p`: handle `k` normally (insert the char, or backspace) and make `p` the pending state.
* `replace text off thenInsert`: replace the pending range `[p.start, p.start + p.len)` with
  `text` (one undo snapshot, via `State.edit (applyReplace · p text off)`), drop the pending
  state; `k` itself is consumed, then if `thenInsert = some k'` handle `k'` normally.
* `cancel k'`: drop the pending state (the typed text stays) and handle `k'` normally. Esc gives
  `cancel .unknown`: the pending is dropped and the key consumed (`.unknown` is a no-op key).
-/

namespace Ideil.Edit.Abbrev
open Ideil.Core
open Ideil.Lang.Abbrev (table)
open Ideil.Term (Key)

/-- First index `i` with `table[i].1 ≥ k` (binary search; `table` is sorted). -/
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

/-- Some key other than `k` starts with `k`. In sorted order such a key directly follows `k`
(or the place `k` would be), so probing that one neighbour suffices. -/
def hasLongerKey (k : String) : Bool :=
  let i := lowerBound k
  let j := match table[i]? with
    | some (k', _, _) => if k' == k then i + 1 else i
    | none => i
  match table[j]? with
  | some (k', _, _) => k'.startsWith k && k' != k
  | none => false

/-- A pending abbreviation: where its `\` is and how much text it covers (the `\` and the
keys typed after it). -/
structure Pending where
  /-- Position of the `\`. -/
  start : Pos
  /-- Length in codepoints, including the `\`. -/
  len : Nat
deriving BEq, Repr, Inhabited

/-- What the caller does with the key given to `step` while an abbreviation is pending. -/
inductive Outcome where
  /-- Handle the key normally (it is inserted / backspaced) and stay pending as `p`. -/
  | keep (p : Pending)
  /-- Replace the pending range with `text`, cursor at `start + cursorOff` (default: after the
  text); the key is consumed, then `thenInsert` (if any) is handled normally. -/
  | replace (text : String) (cursorOff : Option Nat) (thenInsert : Option Key)
  /-- Leave the text as typed, drop the pending state and handle the key normally. -/
  | cancel (thenHandle : Key)
deriving Repr, BEq, Inhabited

/-- Rule 7: a typed `\` (when not pending) starts an abbreviation. -/
def startsPending : Key → Bool
  | .char '\\' => true
  | _ => false

/-- The pending state for a `\` about to be inserted at `cursor`. -/
def Pending.begin (cursor : Pos) : Pending := { start := cursor, len := 1 }

/-- Replace using the exact match for `text`, if any, else `none`. -/
private def finalise (text : String) (thenInsert : Option Key) : Option Outcome :=
  (lookup text).map fun (v, off) => .replace v off thenInsert

/-- One key while an abbreviation is pending. `text` is the buffer text after the `\` (so
`text.length + 1 = p.len` when the caller keeps the two in sync). Rules 1-6 of editor.md §2. -/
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

/-- The pending state still describes the buffer: a `\` at `start` and the cursor at its end.
The caller drops the pending state when this fails (e.g. after an engine-driven edit). -/
def Pending.valid (b : Buffer) (p : Pending) : Bool :=
  let line := b.getLine p.start.line
  p.len ≥ 1 && line.toList[p.start.col]? == some '\\' && p.start.col + p.len ≤ line.length &&
    b.cur == { line := p.start.line, col := p.start.col + p.len }

/-- Outcome helper for the caller, which runs it as `State.edit (applyReplace · p text off)`
for `.replace text off _`: replace `[p.start, p.start + p.len)` on its line with `text` and put
the cursor at `p.start + off` (default: after `text`). Values never contain a newline. -/
def applyReplace (b : Buffer) (p : Pending) (text : String) (cursorOff : Option Nat) : Buffer :=
  let i := p.start.line
  let cs := (b.getLine i).toList
  let line := String.ofList (cs.take p.start.col ++ text.toList ++ cs.drop (p.start.col + p.len))
  let b' := { b with lines := b.lines.set! i line }
  b'.setCursor { line := i, col := p.start.col + cursorOff.getD text.length }

end Ideil.Edit.Abbrev
